class Api::V1::PlacesController < ApplicationsController
  before_action :check_if_authenticated_and_admin_response

  def index
    page = positive_integer_param(:page, default: 1)
    per_page = positive_integer_param(:per_page, default: 25).clamp(1, 100)
    scope = Place.order(:name, :id)
    total_count = scope.count
    total_pages = (total_count.to_f / per_page).ceil
    places = scope.offset((page - 1) * per_page).limit(per_page)
    payload = {
      places: PlaceSerializer.many(places),
      meta: { page: page, per_page: per_page, total_pages: total_pages, total_count: total_count }
    }
    expires_in 1.minute, public: false
    fresh_when etag: payload, public: false
    return if performed?

    render json: {
      places: payload[:places], meta: payload[:meta]
    }, status: :ok
  end

  def create
    place = Place.new
    place.assign_attributes(place_params)
    
    
    if place.save
      render json: {
        place: PlaceSerializer.one(place)
      }, status: :ok
    else 
      render json: {
        error: place.errors.full_messages 
      }, status: :unprocessable_content
    end
  end

  def update
    place = Place.find(params[:id])
    if place
      place.assign_attributes(place_params)
      if place.save
        render json: {
          place: PlaceSerializer.one(place)
        }, status: :ok
      else 
        render json: {
          error: place.errors.full_messages 
        }, status: :unprocessable_content
      end
    end
  end
 
  def destroy
    place = Place.find(params[:id])
    return if place.original
    place.destroy!
    head :no_content
  end
  
  private

  def positive_integer_param(name, default:)
    value = Integer(params[name], 10)
    value.positive? ? value : default
  rescue ArgumentError, TypeError
    default
  end

  def check_if_authenticated_and_admin_response
    if !check_if_authenticated_and_admin
      render json: { authenticated: false, error: "Un Authorized" }, status: :forbidden
    end  
  end

  def place_params
    params.expect(place: [:name, :description, :id, :images, :access_notes, :fare_estimates, :latitude, :longitude, :municipality, :island, :travel_time_note, :source, :access_note, images_attributes: [[:id, :image, :_destroy]]])
  end
end 
